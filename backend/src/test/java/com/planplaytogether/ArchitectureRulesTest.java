package com.planplaytogether;

import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.classes;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.fields;
import static com.tngtech.archunit.lang.syntax.ArchRuleDefinition.noClasses;

import com.tngtech.archunit.core.importer.ImportOption;
import com.tngtech.archunit.junit.AnalyzeClasses;
import com.tngtech.archunit.junit.ArchTest;
import com.tngtech.archunit.lang.ArchRule;

/**
 * Layering rules inside each module (api → service → repository/domain) and the money rule from CLAUDE.md.
 * allowEmptyShould(true) keeps the rules active while modules are still empty.
 */
@AnalyzeClasses(packages = "com.planplaytogether", importOptions = ImportOption.DoNotIncludeTests.class)
class ArchitectureRulesTest {

    @ArchTest
    static final ArchRule controllersDoNotUseRepositories = noClasses()
            .that().resideInAPackage("..api..")
            .should().dependOnClassesThat().resideInAPackage("..repository..")
            .allowEmptyShould(true)
            .because("controllers delegate to services; services own persistence");

    @ArchTest
    static final ArchRule domainDoesNotDependOnApi = noClasses()
            .that().resideInAPackage("..domain..")
            .should().dependOnClassesThat().resideInAPackage("..api..")
            .allowEmptyShould(true)
            .because("entities must not know about DTOs or controllers");

    @ArchTest
    static final ArchRule servicesDoNotDependOnApi = noClasses()
            .that().resideInAPackage("..service..")
            .should().dependOnClassesThat().resideInAPackage("..api..")
            .allowEmptyShould(true)
            .because("services return domain objects or their own result types, not HTTP DTOs");

    @ArchTest
    static final ArchRule controllersAreNamedController = classes()
            .that().areAnnotatedWith(org.springframework.web.bind.annotation.RestController.class)
            .should().haveSimpleNameEndingWith("Controller")
            .andShould().resideInAPackage("..api..")
            .allowEmptyShould(true);

    @ArchTest
    static final ArchRule noFloatingPointMoney = fields()
            .that().haveNameMatching("(?i).*(amount|price|total|balance|share|rate).*")
            .should().notHaveRawType(double.class)
            .andShould().notHaveRawType(Double.class)
            .andShould().notHaveRawType(float.class)
            .andShould().notHaveRawType(Float.class)
            .allowEmptyShould(true)
            .because("money is long minor units and rates are BigDecimal (CLAUDE.md rule 3)");
}
